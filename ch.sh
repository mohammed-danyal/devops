# Setup Environment Variables and initial configuration
export REGION="us-east1"
export ZONE="us-east1-d"
export CLUSTER_NAME="valkyrie-dev"
export IMAGE_NAME="valkyrie-app"
export TAG_V1="v0.0.1"
export TAG_V2="v0.0.2"

gcloud config set compute/zone $ZONE
gcloud config set compute/region $REGION
source <(gsutil cat gs://cloud-training/gsp318/marking/setup_marking_v2.sh)

# Task 1 & 2: Clone repo, create Dockerfile, build, and test locally
gcloud source repos clone valkyrie-app && cd valkyrie-app
cat > Dockerfile <<EOF
FROM golang:1.10
WORKDIR /go/src/app
COPY source .
RUN go install -v
ENTRYPOINT ["app","-single=true","-port=8080"]
EOF
docker build -t ${IMAGE_NAME}:${TAG_V1} .
cd ~/valkyrie-app/marking && ./step1.sh
cd ~/valkyrie-app && docker run -p 8080:8080 --name ${IMAGE_NAME}-container ${IMAGE_NAME}:${TAG_V1} &
cd ~/valkyrie-app/marking && ./step2.sh

# Task 3 & 4: Push image to Container Registry and create Kubernetes deployment
cd ~/valkyrie-app
docker tag ${IMAGE_NAME}:${TAG_V1} gcr.io/${GOOGLE_CLOUD_PROJECT}/${IMAGE_NAME}:${TAG_V1}
docker push gcr.io/${GOOGLE_CLOUD_PROJECT}/${IMAGE_NAME}:${TAG_V1}
sed -i "s#IMAGE_HERE#gcr.io/${GOOGLE_CLOUD_PROJECT}/${IMAGE_NAME}:${TAG_V1}#g" k8s/deployment.yaml
gcloud container clusters get-credentials ${CLUSTER_NAME} --zone ${ZONE}
kubectl create -f k8s/deployment.yaml
kubectl create -f k8s/service.yaml

# Task 5: Update deployment version and scale replicas
git merge origin/kurt-dev --no-edit
docker build -t gcr.io/${GOOGLE_CLOUD_PROJECT}/${IMAGE_NAME}:${TAG_V2} .
docker push gcr.io/${GOOGLE_CLOUD_PROJECT}/${IMAGE_NAME}:${TAG_V2}
kubectl set image deployment/${CLUSTER_NAME} ${IMAGE_NAME}=gcr.io/${GOOGLE_CLOUD_PROJECT}/${IMAGE_NAME}:${TAG_V2}
kubectl scale deployment/${CLUSTER_NAME} --replicas=3

# Task 6: Jenkins pipeline setup (Port-forward and git config)
export JENKINS_POD=$(kubectl get pods -n default -l "app.kubernetes.io/component=jenkins-master" -o jsonpath="{.items[0].metadata.name}")
kubectl port-forward $JENKINS_POD 8080:8080 &
kubectl get secret cd-jenkins -o jsonpath="{.data.jenkins-admin-password}" | base64 --decode
sed -i "s/green/orange/g" source/html.go
sed -i "s/YOUR_PROJECT/$GOOGLE_CLOUD_PROJECT/g" Jenkinsfile
git config --global user.email "student@qwiklabs.net"
git config --global user.name "Student"
git add . && git commit -m "Update application interface styling and pipeline setup" && git push origin master
